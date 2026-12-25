///|
fn Router::dealer(
  self : Router,
  link : Int32,
  p : Peer,
  msg : Message,
) -> Array[Action] raise ProtocolViolation {
  match msg {
    Register(i, opts, proc) => {
      p.require_role("callee")
      if !application_uri(proc) {
        return [Send(link, failure(64, i, "invalid_uri"))]
      }
      if !exact(opts) {
        return [Send(link, failure(64, i, "option_not_allowed"))]
      }
      if self.registrations.contains(proc) {
        return [Send(link, failure(64, i, "procedure_already_exists"))]
      }
      let reg = self.allocate()
      self.registrations[proc] = (link, reg)
      p.procedures[reg] = proc
      [Send(link, Registered(i, reg))]
    }
    Unregister(i, reg) => {
      p.require_role("callee")
      guard p.procedures.remove_and_get(reg) is Some(proc) else {
        return [Send(link, failure(66, i, "no_such_registration"))]
      }
      self.registrations.remove(proc)
      [Send(link, Unregistered(i))]
    }
    Call(i, _, proc, data) => {
      p.require_role("caller")
      if !application_uri(proc) {
        return [Send(link, failure(48, i, "invalid_uri"))]
      }
      guard self.registrations.get(proc) is Some((dest, reg)) &&
        self.peers.get(dest) is Some(callee) &&
        callee.phase == Established else {
        return [Send(link, failure(48, i, "no_such_procedure"))]
      }
      let inv = callee.outgoing
      if callee.invocations.contains(inv) {
        return [Send(link, failure(48, i, "unavailable"))]
      }
      callee.outgoing = next_id(inv)
      callee.invocations[inv] = Some((link, i))
      p.calls[i] = (dest, inv)
      [Send(dest, Invocation(inv, reg, {}, data))]
    }
    Yield(inv, _, data) | ErrorReply(68, inv, _, _, data) => {
      p.require_role("callee")
      guard p.invocations.remove_and_get(inv) is Some(entry) else {
        raise ProtocolViolation("invocation")
      }
      guard entry is Some((dest, req)) && self.peers.get(dest) is Some(caller) else {
        return []
      }
      caller.calls.remove(req)
      if caller.phase != Established {
        return []
      }
      let reply : Message = match msg {
        ErrorReply(_, _, _, reason, _) => ErrorReply(48, req, {}, reason, data)
        _ => ResultReply(req, {}, data)
      }
      [Send(dest, reply)]
    }
    _ => raise ProtocolViolation("dealer direction")
  }
}
