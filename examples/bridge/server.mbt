///|
/// One MoonBit router per host. The JS host supplies a fresh random word per draw.
#export_name("router")
pub fn router(random : () -> UInt64) -> @wamp.Router {
  @wamp.Router::new("lab", random) catch {
    _ => abort("invalid realm")
  }
}

///|
#export_name("attach")
pub fn attach(r : @wamp.Router, link : Int32) -> Unit {
  r.attach(link) catch {
    _ => abort("duplicate transport")
  }
}

///|
fn deliver(
  actions : Array[@wamp.Action],
  send : (Int32, String) -> Unit,
  close : (Int32) -> Unit,
) -> Unit {
  for action in actions {
    match action {
      Send(link, msg) => {
        let frame = msg.encode() catch {
          _ => {
            close(link)
            continue
          }
        }
        send(link, frame)
      }
      Close(link) => close(link)
    }
  }
}

///|
#export_name("dispatch")
pub fn dispatch(
  r : @wamp.Router,
  link : Int32,
  text : String,
  send : (Int32, String) -> Unit,
  close : (Int32) -> Unit,
) -> Unit {
  deliver(r.receive(link, text), send, close)
}

///|
#export_name("detach")
pub fn detach(
  r : @wamp.Router,
  link : Int32,
  send : (Int32, String) -> Unit,
  close : (Int32) -> Unit,
) -> Unit {
  deliver(r.detach(link), send, close)
}

///|
/// A single text frame round trip, useful to compare serializers.
#export_name("transcode")
pub fn transcode(text : String) -> String {
  @wamp.decode(text).encode() catch {
    _ => ""
  }
}
