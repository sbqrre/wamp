///|
priv struct Topic {
  id : Int64
  members : Map[Int32, Bool]
}

///|
fn Router::remove_subscriber(
  self : Router,
  topic : String,
  link : Int32,
) -> Unit {
  let group = self.topics[topic]
  group.members.remove(link)
  if group.members.is_empty() {
    self.topics.remove(topic)
  }
}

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
      let group = match self.topics.get(topic) {
        Some(existing) => existing
        None => {
          let created : Topic = { id: self.allocate(), members: {}, }
          self.topics[topic] = created
          created
        }
      }
      group.members[link] = true
      p.subscriptions[group.id] = topic
      [Send(link, Subscribed(i, group.id))]
    }
    Unsubscribe(i, sub) => {
      p.require_role("subscriber")
      guard p.subscriptions.remove_and_get(sub) is Some(topic) else {
        return [Send(link, failure(34, i, "no_such_subscription"))]
      }
      self.remove_subscriber(topic, link)
      [Send(link, Unsubscribed(i))]
    }
    Publish(i, opts, topic, data) => {
      p.require_role("publisher")
      let ack = opts.get("acknowledge") is Some(True)
      let out : Array[Action] = []
      if data is Opaque(_) {
        raise ProtocolViolation("opaque publication without negotiation")
      }
      if !application_uri(topic) {
        let reason = "invalid_uri"
        if ack {
          out.push(Send(link, failure(16, i, reason)))
        }
        return out
      }
      let publication = self.global_id()
      if ack {
        out.push(Send(link, Published(i, publication)))
      }
      if self.topics.get(topic) is Some(group) {
        for dest in group.members.keys() {
          if dest != link && self.phase(dest) == Established {
            out.push(Send(dest, Event(group.id, publication, {}, data)))
          }
        }
      }
      out
    }
    _ => raise ProtocolViolation("broker direction")
  }
}
