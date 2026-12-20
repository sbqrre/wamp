///|
/// Simulate a reliable ordered transport with only the public interface.
fn exchange(
  router : @wamp.Router,
  clients : Array[@wamp.Client],
  source : Int32,
  request : @wamp.Message,
  target : Int32,
) -> @wamp.Message raise {
  let out = router.receive(source, request.encode())
  guard out is [Send(dest, msg)] && dest == target else {
    fail("wrong destination")
  }
  let step = clients[target].receive(msg.encode())
  guard step.received is Some(delivered) && step.reply == None else {
    fail("delivery failed")
  }
  delivered
}

///|
test "six roles across two peers with crossed invocation IDs and revocation" {
  let mut word = 10UL
  let r = @wamp.Router::new("lab", fn() {
    word = word + 1
    word
  })
  let a = @wamp.Client::new()
  let b = @wamp.Client::new()
  let clients = [a, b]
  for id, c in clients {
    r.attach(id)
    ignore(exchange(r, clients, id, c.join("lab"), id))
    assert_true(c.phase() == Established && c.session_id() is Some(_))
  }
  guard exchange(r, clients, 0, a.request(Subscribe("app.news")), 0)
    is Subscribed(1, sub) else {
    fail("subscribe")
  }
  let content : @wamp.Payload = Keywords([], { "greeting": "你好" })
  assert_true(
    exchange(
      r,
      clients,
      1,
      b.request(Publish("app.news", content, acknowledge=false)),
      0,
    ) ==
    Event(sub, 14, {}, content),
  )
  guard exchange(r, clients, 1, b.request(Register("app.echo")), 1)
    is Registered(2, reg) else {
    fail("register")
  }
  guard exchange(r, clients, 0, a.request(Register("app.fail")), 0)
    is Registered(2, _) else {
    fail("register")
  }
  assert_true(
    exchange(r, clients, 0, a.request(Call("app.echo", content)), 1) ==
    Invocation(1, reg, {}, content),
  )
  assert_true(
    exchange(r, clients, 1, b.request(Call("app.fail", Absent)), 0)
    is Invocation(1, _, _, _),
  )
  assert_true(
    exchange(r, clients, 0, a.respond(1, content, error_uri="app.error"), 1) ==
    ErrorReply(48, 3, {}, "app.error", content),
  )
  assert_true(
    exchange(r, clients, 1, b.respond(1, content), 0) ==
    ResultReply(3, {}, content),
  )
  assert_true(
    exchange(r, clients, 0, a.request(Unsubscribe(sub)), 0) == Unsubscribed(4),
  )
  assert_true(
    exchange(r, clients, 1, b.request(Unregister(reg)), 1) == Unregistered(4),
  )
  assert_true(a.topic(sub) == None && b.procedure(reg) == None)
  assert_true(
    exchange(r, clients, 0, a.request(Call("app.echo", Absent)), 0) ==
    ErrorReply(48, 5, {}, "wamp.error.no_such_procedure", Absent),
  )
  guard r.shutdown(0) is [Send(0, bye)] else { fail("shutdown") }
  guard a.receive(bye.encode()).reply is Some(reply) else { fail("response") }
  assert_true(r.receive(0, reply.encode()) == [Close(0)])
  assert_true(a.phase() == Closed && r.phase(0) == Closed)
}

///|
test "only the addressed callee can finish an invocation" {
  let mut word = 0UL
  let r = @wamp.Router::new("lab", fn() {
    word = word + 1
    word
  })
  let clients = [@wamp.Client::new(), @wamp.Client::new(), @wamp.Client::new()]
  for id, c in clients {
    r.attach(id)
    ignore(exchange(r, clients, id, c.join("lab"), id))
  }
  ignore(exchange(r, clients, 0, clients[0].request(Register("app.echo")), 0))
  ignore(
    exchange(r, clients, 1, clients[1].request(Call("app.echo", Absent)), 0),
  )
  assert_true(
    r.receive(2, "[70,1,{}]")
    is [Send(2, Abort(_, "wamp.error.protocol_violation", _)), Close(2)],
  )
  assert_true(
    exchange(r, clients, 0, clients[0].respond(1, Absent), 1) ==
    ResultReply(1, {}, Absent),
  )
}

///|
test "invalid binary inside nested payloads must not pass as an application string" {
  let frame = "[48,1,{},\"app.echo\",[{\"blob\":\"\\u0000!bad\"}]]"
  let accepted = try {
    ignore(@wamp.decode(frame))
    true
  } catch {
    _ => false
  }
  assert_true(!accepted)
}

///|
test "role feature flags cannot use JSON integers" {
  let c = @wamp.Client::new()
  ignore(c.join("lab"))
  let step = c.receive(
    "[2,3,{\"roles\":{\"broker\":{\"features\":{\"publisher_exclusion\":1}}}}]",
  )
  assert_true(step.reply is Some(Abort(_, "wamp.error.protocol_violation", _)))
}
