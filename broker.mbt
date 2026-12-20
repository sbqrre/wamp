///|
fn Router::broker(
  self : Router,
  link : Int32,
  p : Peer,
  msg : Message,
) -> Array[Action] raise ProtocolViolation {
  match msg {
    Subscribe(i, opts, topic) => {
      p.require_role("subscriber")
      if !application_uri(topic) {
        return [Send(link, failure(32, i, "invalid_uri"))]
      }
      if !exact(opts) {
        return [Send(link, failure(32, i, "option_not_allowed"))]
      }
      let sub = match self.topics.get(topic) {
        Some(id) => id
        None => {
          let id = self.allocate()
          self.topics[topic] = id
          id
        }
      }
      p.subscriptions[sub] = topic
      [Send(link, Subscribed(i, sub))]
    }
    Unsubscribe(i, sub) => {
      p.require_role("subscriber")
      guard p.subscriptions.remove_and_get(sub) is Some(topic) else {
        return [Send(link, failure(34, i, "no_such_subscription"))]
      }
      self.prune(topic, sub)
      [Send(link, Unsubscribed(i))]
    }
    Publish(i, opts, topic, data) => {
      p.require_role("publisher")
      let ack = opts.get("acknowledge") is Some(True)
      let out : Array[Action] = []
      if !application_uri(topic) || data is Opaque(_) {
        let reason = if !application_uri(topic) {
          "invalid_uri"
        } else {
          "option_not_allowed"
        }
        if ack {
          out.push(Send(link, failure(16, i, reason)))
        }
        return out
      }
      let publication = self.global_id()
      if ack {
        out.push(Send(link, Published(i, publication)))
      }
      if self.topics.get(topic) is Some(sub) {
        for dest, peer in self.peers {
          if dest != link &&
            peer.phase == Established &&
            peer.subscriptions.contains(sub) {
            out.push(Send(dest, Event(sub, publication, {}, data)))
          }
        }
      }
      out
    }
    _ => raise ProtocolViolation("broker direction")
  }
}
