///|
#export_name("client")
pub fn client() -> @wamp.Client {
  @wamp.Client::new()
}

///|
#export_name("join")
pub fn join(c : @wamp.Client) -> String {
  c.join("lab").encode() catch {
    _ => abort("join once per connection")
  }
}

///|
/// The service subscribes before registering so registration signals readiness.
fn react(
  c : @wamp.Client,
  msg : @wamp.Message,
  service : Bool,
  send : (String) -> Unit,
) -> String raise @wamp.ProtocolViolation {
  match msg {
    Welcome(_, _) =>
      if service {
        send(c.request(Subscribe("demo.greeting")).encode())
      } else {
        send(
          c
          .request(Publish("demo.greeting", Args(["你好"]), acknowledge=true))
          .encode(),
        )
      }
    Subscribed(_, _) => send(c.request(Register("demo.echo")).encode())
    Registered(_, _) => return "ready"
    Published(_, _) =>
      send(
        c.request(Call("demo.echo", Keywords([], { "answer": 42 }))).encode(),
      )
    Event(_, _, _, Args([String("你好")])) => return "event"
    Invocation(id, _, _, data) => send(c.respond(id, data).encode())
    ResultReply(_, _, Keywords([], kw)) if kw.get("answer")
      is Some(Number(42, ..)) => {
      send(c.leave().encode())
      return "result"
    }
    Abort(_, _, _) => return "aborted"
    Goodbye(_, _) => return "done"
    _ => return "unexpected frame"
  }
  "continue"
}

///|
#export_name("advance")
pub fn advance(
  c : @wamp.Client,
  text : String,
  service : Bool,
  send : (String) -> Unit,
) -> String {
  let step = c.receive(text)
  if step.reply is Some(reply) {
    let frame = reply.encode() catch { _ => return "encode error" }
    send(frame)
  }
  guard step.received is Some(msg) else {
    return if c.phase() == Closing { "continue" } else { "invalid frame" }
  }
  react(c, msg, service, send) catch {
    _ => "client error"
  }
}

///|
#export_name("leave")
pub fn leave(c : @wamp.Client) -> String {
  c.leave().encode() catch {
    _ => abort("client is not open")
  }
}
