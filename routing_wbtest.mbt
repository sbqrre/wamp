///|
fn fixture() -> Router raise {
  let mut word = 0UL
  let r = Router::new("lab", fn() {
    word = word + 1
    word
  })
  for i in 1..<=3 {
    r.attach(i)
    let out = r.receive(
      i, "[1,\"lab\",{\"roles\":{\"subscriber\":{},\"publisher\":{},\"caller\":{},\"callee\":{}}}]",
    )
    assert_true(out is [Send(_, Welcome(_, _))])
  }
  r
}

///|
fn route(r : Router, link : Int32, m : Message) -> Array[Action] raise {
  r.receive(link, m.encode())
}

///|
test "HELLO first, second HELLO is fatal and drops every resource" {
  let r = fixture()
  r.attach(4)
  assert_true(
    route(r, 4, Subscribe(1, {}, "a")) ==
    [Send(4, abort_frame("protocol_violation")), Close(4)],
  )
  assert_true(route(r, 4, Hello("lab", { "roles": { "caller": {} } })) == [])
  ignore(route(r, 1, Subscribe(1, {}, "a")))
  ignore(route(r, 1, Register(2, {}, "x")))
  assert_true(
    route(r, 1, Hello("lab", { "roles": { "caller": {} } })) ==
    [Send(1, abort_frame("protocol_violation")), Close(1)],
  )
  assert_true(r.topics.is_empty() && r.registrations.is_empty())
}

///|
test "realm mismatch, invalid roles, unannounced role, malformed frame" {
  let r = fixture()
  r.attach(4)
  assert_true(
    route(r, 4, Hello("other", { "roles": { "caller": {} } })) ==
    [Send(4, abort_frame("no_such_realm")), Close(4)],
  )
  r.attach(4)
  assert_true(
    r.receive(4, "[1,\"lab\",{\"roles\":{}}]")
    is [Send(_, Abort(_, _, _)), Close(4)],
  )
  r.attach(4)
  ignore(route(r, 4, Hello("lab", { "roles": { "caller": {} } })))
  assert_true(
    route(r, 4, Subscribe(1, {}, "a")) is [Send(_, Abort(_, _, _)), Close(4)],
  )
  assert_true(
    r.receive(1, "[") == [Send(1, abort_frame("protocol_violation")), Close(1)],
  )
}

///|
test "two directions of shutdown, late traffic and one-way ABORT" {
  let r = fixture()
  assert_true(
    route(r, 1, Goodbye({}, "app.done")) == [Send(1, farewell()), Close(1)],
  )
  assert_true(r.shutdown(2) is [Send(2, Goodbye(_, _))])
  assert_true(route(r, 2, Subscribe(1, {}, "a")) == [])
  assert_true(route(r, 2, farewell()) == [Close(2)])
  assert_true(route(r, 3, Abort({}, "app.error", Absent)) == [Close(3)])
}

///|
test "duplicate subscription, self-exclusion, pair ordering and acknowledgement" {
  let r = fixture()
  for link in 1..<=3 {
    assert_true(
      route(r, link, Subscribe(1, {}, "A-b")) == [Send(link, Subscribed(1, 1))],
    )
  }
  assert_true(
    route(r, 2, Subscribe(2, {}, "A-b")) == [Send(2, Subscribed(2, 1))],
  )
  for i in 2..<=4 {
    let opts : Dict = match i {
      2 => {}
      3 => { "acknowledge": false }
      _ => { "acknowledge": true, "future": [0] }
    }
    let data : Payload = Keywords([], { "n": Json::number(i.to_double()) })
    let out = route(r, 1, Publish(i.to_int64(), opts, "A-b", data))
    let pubid = i.to_int64() + 3
    let expected : Array[Action] = if i == 4 {
      [Send(1, Published(4, pubid))]
    } else {
      []
    }
    for dest in 2..<=3 {
      expected.push(Send(dest, Event(1, pubid, {}, data)))
    }
    assert_true(out == expected)
  }
  assert_true(route(r, 2, Unsubscribe(3, 1)) == [Send(2, Unsubscribed(3))])
  assert_true(
    route(r, 2, Unsubscribe(4, 1)) ==
    [Send(2, failure(34, 4, "no_such_subscription"))],
  )
  assert_true(
    route(r, 1, Publish(5, {}, "A-b", Absent)) is [Send(3, Event(1, _, _, _))],
  )
}

///|
test "bad URI is correlated and unacknowledged publication failure stays silent" {
  let r = fixture()
  assert_true(
    r.receive(1, "[32,1,{},\"a..b\"]") ==
    [Send(1, failure(32, 1, "invalid_uri"))],
  )
  assert_true(r.receive(1, "[16,2,{},\"wamp.app\"]") == [])
  assert_true(
    r.receive(1, "[16,3,{\"acknowledge\":true},\"bad#\"]") ==
    [Send(1, failure(16, 3, "invalid_uri"))],
  )
  assert_true(
    route(r, 1, Subscribe(4, { "match": "prefix" }, "a")) ==
    [Send(1, failure(32, 4, "option_not_allowed"))],
  )
}

///|
test "ordered invocations, reverse completion, independent request spaces" {
  let r = fixture()
  assert_true(route(r, 2, Register(1, {}, "x")) == [Send(2, Registered(1, 1))])
  assert_true(
    route(r, 1, Register(1, {}, "x")) ==
    [Send(1, failure(64, 1, "procedure_already_exists"))],
  )
  assert_true(
    route(r, 1, Unregister(2, 1)) ==
    [Send(1, failure(66, 2, "no_such_registration"))],
  )
  let data : Payload = Keywords([true], { "key": null })
  assert_true(
    route(r, 1, Call(3, {}, "x", data)) == [Send(2, Invocation(1, 1, {}, data))],
  )
  assert_true(
    route(r, 3, Call(1, {}, "x", Absent)) ==
    [Send(2, Invocation(2, 1, {}, Absent))],
  )
  assert_true(route(r, 2, Unregister(2, 1)) == [Send(2, Unregistered(2))])
  assert_true(
    route(r, 2, ErrorReply(68, 2, {}, "app.fail", data)) ==
    [Send(3, ErrorReply(48, 1, {}, "app.fail", data))],
  )
  assert_true(
    route(r, 2, Yield(1, {}, data)) == [Send(1, ResultReply(3, {}, data))],
  )
  assert_true(
    route(r, 1, Call(4, {}, "x", Absent)) ==
    [Send(1, failure(48, 4, "no_such_procedure"))],
  )
  assert_true(
    route(r, 2, Yield(1, {}, data)) is [Send(_, Abort(_, _, _)), Close(2)],
  )
}

///|
test "caller loss tolerates late result even on reused link, callee loss cancels calls" {
  let r = fixture()
  ignore(route(r, 2, Register(1, {}, "x")))
  ignore(route(r, 1, Call(1, {}, "x", Absent)))
  assert_true(r.detach(1) == [])
  r.attach(1)
  assert_true(route(r, 2, Yield(1, {}, Absent)) == [])
  ignore(route(r, 3, Call(1, {}, "x", Absent)))
  assert_true(r.detach(2) == [Send(3, failure(48, 1, "cancelled"))])
}

///|
test "disconnect isolates crossed calls and identical invocation IDs on distinct callees" {
  let r = fixture()
  ignore(route(r, 1, Register(1, {}, "one")))
  ignore(route(r, 2, Register(1, {}, "two")))
  ignore(route(r, 3, Register(1, {}, "three")))
  for (req, proc, dest) in [(2L, "two", 2), (3L, "three", 3)] {
    guard route(r, 1, Call(req, {}, proc, Absent))
      is [Send(target, Invocation(1, _, _, _))] else {
      fail("expected first invocation on each callee")
    }
    assert_eq(target, dest)
  }
  ignore(route(r, 2, Call(2, {}, "one", Absent)))
  ignore(route(r, 3, Call(2, {}, "two", Absent)))
  assert_true(r.detach(1) == [Send(2, failure(48, 2, "cancelled"))])
  assert_true(r.peers[2].calls.is_empty())
  // A replacement caller can issue CALL 2 while both old replies are in flight.
  r.attach(1)
  ignore(route(r, 1, Hello("lab", { "roles": { "caller": {} } })))
  ignore(route(r, 1, Call(1, {}, "missing", Absent)))
  ignore(route(r, 1, Call(2, {}, "two", Absent)))
  assert_true(route(r, 2, Yield(1, {}, Absent)) == [])
  assert_true(route(r, 3, ErrorReply(68, 1, {}, "app.late", Absent)) == [])
  assert_true(
    route(r, 2, Yield(3, {}, Absent)) == [Send(1, ResultReply(2, {}, Absent))],
  )
  assert_true(
    route(r, 2, Yield(2, {}, Absent)) == [Send(3, ResultReply(2, {}, Absent))],
  )
  for peer in r.peers.values() {
    assert_true(peer.calls.is_empty() && peer.invocations.is_empty())
  }
}

///|
test "strict sequencing, independent wrap at 2^53 and mirrored replies" {
  let r = fixture()
  assert_true(
    route(r, 3, Call(2, {}, "x", Absent)) is [Send(_, Abort(_, _, _)), Close(3)],
  )
  ignore(route(r, 1, Register(1, {}, "x")))
  let p = r.peers[1]
  p.incoming = MAX_ID
  p.outgoing = MAX_ID
  for i in [MAX_ID, 1L] {
    assert_true(
      route(r, 1, Call(i, {}, "x", Absent)) ==
      [Send(1, Invocation(i, 1, {}, Absent))],
    )
    assert_true(
      route(r, 1, Yield(i, {}, Absent)) == [Send(1, ResultReply(i, {}, Absent))],
    )
  }
  assert_eq(p.incoming, 2L)
  assert_eq(p.outgoing, 2L)
}

///|
test "uniform bit projection includes endpoints, resamples collisions and bounds bad entropy" {
  let mut n = 0
  let r = Router::new("lab", fn() {
    n = n + 1
    if n <= 2 {
      0UL
    } else {
      0xffffffffffffffffUL
    }
  })
  let hello : Message = Hello("lab", { "roles": { "subscriber": {} } })
  for i in 1..<=3 {
    r.attach(i)
  }
  assert_true(route(r, 1, hello) is [Send(1, Welcome(1, _))])
  guard route(r, 2, hello) is [Send(2, Welcome(s, _))] else {
    fail("collision")
  }
  assert_eq(s, MAX_ID)
  assert_true(route(r, 3, hello) is [Send(_, Abort(_, _, _)), Close(3)])
}

///|
test "no opaque publication in a Basic session, even when unacknowledged" {
  let r = fixture()
  for i in 1..<=2 {
    let ack = if i == 1 { "true" } else { "false" }
    let frame = "[16,1,{\"enc_algo\":\"cryptobox\",\"acknowledge\":" +
      ack +
      "},\"topic\",\"\\u0000YQ==\"]"
    ignore(decode(frame))
    assert_true(
      r.receive(i, frame) ==
      [Send(i, abort_frame("protocol_violation")), Close(i)],
    )
    assert_true(r.phase(i) == Closed)
  }
}

///|
test "binary topic is a type violation and cannot create a subscription" {
  let r = fixture()
  let out = r.receive(1, "[32,1,{},\"\\u0000YQ==\"]")
  assert_true(out == [Send(1, abort_frame("protocol_violation")), Close(1)])
  assert_true(r.topics.is_empty())
}

///|
test "topic membership follows sessions across close, link reuse and last unsubscribe" {
  let r = fixture()
  for link in [2, 3] {
    assert_true(
      route(r, link, Subscribe(1, {}, "sensors")) ==
      [Send(link, Subscribed(1, 1))],
    )
  }
  let old = r.peers[2].session
  ignore(r.shutdown(2))
  assert_true(r.sessions.contains(old))
  assert_true(
    route(r, 1, Publish(1, {}, "sensors", Absent))
    is [Send(3, Event(1, _, _, _))],
  )
  assert_true(route(r, 2, farewell()) == [Close(2)])
  assert_true(!r.sessions.contains(old))
  r.attach(2)
  ignore(route(r, 2, Hello("lab", { "roles": { "subscriber": {} } })))
  assert_true(r.phase(2) == Established)
  assert_true(
    route(r, 1, Publish(2, {}, "sensors", Absent))
    is [Send(3, Event(1, _, _, _))],
  )
  assert_true(route(r, 3, Unsubscribe(2, 1)) == [Send(3, Unsubscribed(2))])
  assert_true(r.topics.is_empty())
  assert_true(
    route(r, 2, Subscribe(1, {}, "sensors")) == [Send(2, Subscribed(1, 2))],
  )
  assert_true(
    route(r, 1, Publish(3, {}, "sensors", Absent))
    is [Send(2, Event(2, _, _, _))],
  )
  for link in 1..<=3 {
    ignore(r.detach(link))
  }
  assert_true(r.sessions.is_empty() && r.topics.is_empty())
}
